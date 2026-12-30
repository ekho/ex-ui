import dark from './logo-dark.png?inline';
import light from './logo-light.png?inline';

export default function BrandMark({ isDark, width }: { isDark: boolean; width: number }) {
  return <img src={isDark ? dark : light} width={width} height={width / 2} alt="ex-ui" />;
}
